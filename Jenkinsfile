pipeline {
    agent { label 'rootless-docker' }

    options {
        timestamps()
        timeout(time: 40, unit: 'MINUTES')
        disableConcurrentBuilds()
    }

    parameters {
        choice(
            name: 'ACTION',
            choices: ['plan', 'apply', 'destroy'],
            description: 'Terraform action to execute (use destroy when finished testing to save Azure credits)'
        )
        string(
            name: 'DOCKERHUB_USER',
            defaultValue: 'dasuni25',
            description: 'Docker Hub username'
        )
        string(
            name: 'IMAGE_TAG',
            defaultValue: 'latest',
            description: 'Docker image tag to build, push, and deploy'
        )
        string(
            name: 'TFSTATE_RG',
            defaultValue: 'medicore-tfstate-rg',
            description: 'Azure Resource Group containing the Terraform state Storage Account'
        )
        string(
            name: 'TFSTATE_ACCOUNT',
            defaultValue: 'medicoretfstate25',
            description: 'Azure Storage Account name for Terraform remote state (must contain a tfstate container)'
        )
    }

    environment {
        TF_IMAGE                  = 'hashicorp/terraform:1.17.2'
        TF_DIR                    = 'terraform'
        TF_IN_AUTOMATION          = 'true'
        TF_INPUT                  = 'false'
        DOCKERHUB_USER            = "${params.DOCKERHUB_USER}"
        IMAGE_TAG                 = "${params.IMAGE_TAG}"
        ANSIBLE_HOST_KEY_CHECKING = 'False'
    }

    stages {
        stage('Checkout Code') {
            steps {
                checkout scm
                script {
                    def ip = sh(returnStdout: true, script: 'curl -fsS https://api.ipify.org').trim()
                    env.TF_VAR_admin_cidrs = "[\"${ip}/32\"]"
                    echo "Allowed SSH CIDR for this build: ${env.TF_VAR_admin_cidrs}"
                }
            }
        }

        stage('CI - Build Docker Images') {
            when { expression { params.ACTION == 'apply' } }
            steps {
                sh '''
                    whoami
                    docker context show
                    docker compose build
                '''
            }
        }

        stage('CI - Push to Docker Hub') {
            when { expression { params.ACTION == 'apply' } }
            steps {
                withCredentials([usernamePassword(
                    credentialsId: 'DOCKER_HUB',
                    usernameVariable: 'DOCKER_USER',
                    passwordVariable: 'DOCKER_PASS'
                )]) {
                    sh '''
                        echo "$DOCKER_PASS" | docker login -u "$DOCKER_USER" --password-stdin

                        docker tag "medicore-frontend:${IMAGE_TAG}" "${DOCKERHUB_USER}/medicore-frontend:${IMAGE_TAG}"
                        docker push "${DOCKERHUB_USER}/medicore-frontend:${IMAGE_TAG}"

                        docker tag "medicore-backend:${IMAGE_TAG}" "${DOCKERHUB_USER}/medicore-backend:${IMAGE_TAG}"
                        docker push "${DOCKERHUB_USER}/medicore-backend:${IMAGE_TAG}"

                        docker pull mongo:7
                        docker tag mongo:7 "${DOCKERHUB_USER}/medicore-db:${IMAGE_TAG}"
                        docker push "${DOCKERHUB_USER}/medicore-db:${IMAGE_TAG}"

                        docker logout
                    '''
                }
            }
        }

        stage('CD - Terraform Init') {
            steps {
                script {
                    withAzure {
                        tf("init -reconfigure " +
                           "-backend-config=resource_group_name=${params.TFSTATE_RG} " +
                           "-backend-config=storage_account_name=${params.TFSTATE_ACCOUNT} " +
                           "-backend-config=container_name=tfstate " +
                           "-backend-config=key=medicore.tfstate")
                        tf('validate')
                    }
                }
            }
        }

        stage('CD - Terraform Plan') {
            steps {
                script {
                    withAzure {
                        tf(params.ACTION == 'destroy' ? 'plan -destroy -out=tfplan' : 'plan -out=tfplan')
                    }
                }
            }
        }

        stage('CD - Terraform Apply') {
            when { expression { params.ACTION in ['apply', 'destroy'] } }
            steps {
                script {
                    withAzure {
                        tf('apply tfplan')
                        if (params.ACTION == 'apply') {
                            env.VM_IP   = tfOutput('public_ip')
                            env.VM_USER = tfOutput('admin_username')
                            env.APP_URL = tfOutput('app_url')
                            echo "Azure VM Public IP: ${env.VM_IP}"
                            echo "MediCore App URL: ${env.APP_URL}"
                        }
                    }
                }
            }
        }

        stage('CD - Ansible Deploy') {
            when { expression { params.ACTION == 'apply' } }
            steps {
                withCredentials([
                    sshUserPrivateKey(credentialsId: 'medicore-azure-ssh-key', keyFileVariable: 'SSH_KEY')
                ]) {
                    sh '''
                        chmod 600 "$SSH_KEY" || true
                        echo "Waiting for SSH on ${VM_IP}:22..."
                        for i in $(seq 1 30); do
                            ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -i "$SSH_KEY" "${VM_USER}@${VM_IP}" true && break
                            sleep 5
                        done

                        ANSIBLE_CONFIG="$WORKSPACE/ansible/ansible.cfg" \
                        ansible-playbook \
                            -i "${VM_IP}," \
                            -u "${VM_USER}" \
                            --private-key "$SSH_KEY" \
                            -e "dockerhub_user=${DOCKERHUB_USER}" \
                            -e "image_tag=${IMAGE_TAG}" \
                            ansible/playbook.yml
                    '''
                }
            }
        }

        stage('CD - Smoke Test') {
            when { expression { params.ACTION == 'apply' } }
            steps {
                sh '''
                    echo "Running smoke test against ${APP_URL}/api/health"
                    for i in $(seq 1 30); do
                        curl -fsS "${APP_URL}/api/health" && echo "" && exit 0
                        sleep 10
                    done
                    echo "Smoke test failed for ${APP_URL}/api/health"
                    exit 1
                '''
            }
        }
    }

    post {
        always {
            sh 'rm -f "$TF_DIR/tfplan"'
        }
        success {
            echo "MediCore CI/CD pipeline (${params.ACTION}) completed successfully!"
        }
        failure {
            echo "MediCore CI/CD pipeline (${params.ACTION}) failed. Please check console logs for details."
        }
    }
}

def withAzure(Closure body) {
    withCredentials([
        string(credentialsId: 'ARM_CLIENT_ID',       variable: 'ARM_CLIENT_ID'),
        string(credentialsId: 'ARM_CLIENT_SECRET',   variable: 'ARM_CLIENT_SECRET'),
        string(credentialsId: 'ARM_TENANT_ID',       variable: 'ARM_TENANT_ID'),
        string(credentialsId: 'ARM_SUBSCRIPTION_ID', variable: 'ARM_SUBSCRIPTION_ID'),
        sshUserPrivateKey(credentialsId: 'medicore-azure-ssh-key', keyFileVariable: 'SSH_KEY')
    ]) {
        def pubKey = sh(returnStdout: true, script: 'ssh-keygen -y -P "" -f "$SSH_KEY"').trim()
        withEnv(["TF_VAR_ssh_public_key=${pubKey}"]) {
            body()
        }
    }
}

def tfCmd(String args) {
    return """
        docker run --rm \\
            -v "\$WORKSPACE:/work" -w "/work/\$TF_DIR" \\
            -e TF_IN_AUTOMATION -e TF_INPUT \\
            -e ARM_CLIENT_ID -e ARM_CLIENT_SECRET -e ARM_TENANT_ID -e ARM_SUBSCRIPTION_ID \\
            -e TF_VAR_admin_cidrs -e TF_VAR_ssh_public_key \\
            "\$TF_IMAGE" ${args}
    """
}

def tf(String args) {
    sh tfCmd(args)
}

def tfOutput(String name) {
    return sh(returnStdout: true, script: tfCmd("output -raw ${name}")).trim()
}
