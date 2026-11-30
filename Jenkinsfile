pipeline {
    agent { label 'rootless-docker' }

    options {
        timestamps()
    }

    environment {
        DOCKERHUB_USER            = 'dasuni25'
        ARM_SUBSCRIPTION_ID       = credentials('ARM_SUBSCRIPTION_ID')
        ARM_CLIENT_ID             = credentials('ARM_CLIENT_ID')
        ARM_CLIENT_SECRET         = credentials('ARM_CLIENT_SECRET')
        ARM_TENANT_ID             = credentials('ARM_TENANT_ID')
        ANSIBLE_HOST_KEY_CHECKING = 'False'
    }

    stages {
        stage('Checkout Code') {
            steps {
                checkout scm
            }
        }

        stage('CI - Build Docker Images') {
            steps {
                sh '''
                    whoami
                    docker context show
                    docker compose build
                '''
            }
        }

        stage('CI - Push to Docker Hub') {
            steps {
                withCredentials([usernamePassword(
                    credentialsId: 'DOCKER_HUB',
                    usernameVariable: 'DOCKER_USER',
                    passwordVariable: 'DOCKER_PASS'
                )]) {
                    sh '''
                        echo "$DOCKER_PASS" | docker login -u "$DOCKER_USER" --password-stdin

                        docker tag medicore-frontend:latest $DOCKERHUB_USER/medicore-frontend:latest
                        docker push $DOCKERHUB_USER/medicore-frontend:latest

                        docker tag medicore-backend:latest $DOCKERHUB_USER/medicore-backend:latest
                        docker push $DOCKERHUB_USER/medicore-backend:latest

                        docker pull mongo:7
                        docker tag mongo:7 $DOCKERHUB_USER/medicore-db:latest
                        docker push $DOCKERHUB_USER/medicore-db:latest

                        docker logout
                    '''
                }
            }
        }

        stage('CD - Terraform Provision Azure VM') {
            steps {
                dir('terraform') {
                    sh '''
                        rm -f medicore_key medicore_key.pub
                        ssh-keygen -t rsa -b 4096 -f medicore_key -N ""
                        PUB_KEY=$(cat medicore_key.pub)
                        terraform init
                        terraform apply -auto-approve -var="ssh_public_key=${PUB_KEY}"
                    '''
                }
            }
        }

        stage('CD - Ansible Deploy MediCore Containers') {
            steps {
                script {
                    def vmIp = sh(script: "terraform -chdir=terraform output -raw vm_public_ip", returnStdout: true).trim()
                    echo "Azure VM Public IP: ${vmIp}"

                    writeFile file: 'ansible/hosts.ini', text: """[azure_vm]
${vmIp} ansible_user=azureuser ansible_ssh_private_key_file=terraform/medicore_key ansible_ssh_common_args='-o StrictHostKeyChecking=no'
"""
                    sh '''
                        chmod 600 terraform/medicore_key
                        echo "Waiting 30 seconds for Azure VM SSH to be fully ready..."
                        sleep 30
                        ansible-playbook -i ansible/hosts.ini ansible/playbook.yml
                    '''
                    echo "===================================================="
                    echo "MediCore Live URL: http://${vmIp}:8082"
                    echo "===================================================="
                }
            }
        }
    }

    post {
        success {
            echo 'MediCore CI/CD pipeline completed successfully! All 3 Docker images built, pushed to Docker Hub, and deployed to Azure VM!'
        }
        failure {
            echo 'MediCore CI/CD pipeline failed. Please check console logs for details.'
        }
    }
}
